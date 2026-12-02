import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/postage_stamp_reveal/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/postage_stamp_reveal/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/postage_stamp_reveal/postage_stamp_reveal.dart';

import '../support/port_support.dart';

typedef _M = PostageStampMotion;

// The panel sits in the middle of the phone: 340 x 420 around (196.5, 62 + (852 - 96) / 2).
const _centre = Offset(196.5, 440);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(PostageStampReveal));

void main() {
  test(
    'the script slides, opens, closes and comes back to the first place',
    () {
      final pos = PostageStampTrack(), open = PostageStampTrack();
      _M.replay(pos, open, 0, 2.2);
      expect(pos.at(2.2), closeTo(1, .01));
      _M.replay(pos, open, 0, 4.2);
      expect(open.at(4.2), closeTo(1, .02));
      _M.replay(pos, open, 0, 8.39);
      expect(pos.at(8.39), closeTo(3, 1e-4));
      expect(open.at(8.39), closeTo(0, 1e-4));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PostageStampReveal(previewTime: t),
      loop: PostageStampReveal.loop,
      between: [1.0, 3.2, 5.0, 6.3],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo slides to the next place at 0.8 s', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PostageStampRevealDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(_state(tester).pos, 0);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(_state(tester).pos as double, closeTo(1, .02));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap opens the place; a swipe moves to the next one', (
    tester,
  ) async {
    await preparePort(tester);
    final opened = <int>[], selected = <int>[];
    await tester.pumpWidget(
      portView(
        Center(
          child: SizedBox(
            height: 520,
            child: PostageStampReveal(
              autoPlay: false,
              onOpen: opened.add,
              onSelect: selected.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tapAt(_centre);
    await tester.pump();
    await _frames(tester, 1.5);
    expect(opened, [0]);
    expect(_state(tester).open as double, closeTo(1, .01));
    await tester.tapAt(_centre);
    await _frames(tester, 1.5);
    expect(_state(tester).open as double, closeTo(0, .01));

    final gesture = await tester.startGesture(_centre);
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(
        const Offset(-15, 0),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 180));
    await _frames(tester, 1.5);
    expect(selected, [1]);
    expect(_state(tester).pos as double, closeTo(1, .01));
    expect(tester.takeException(), isNull);
    await _frames(tester, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first place; a tap still opens it', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PostageStampRevealDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_centre);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(_state(tester).open as double, closeTo(1, .001));
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
