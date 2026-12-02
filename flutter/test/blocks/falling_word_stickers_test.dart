import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/falling_word_stickers/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/falling_word_stickers/falling_word_stickers.dart';

import '../support/port_support.dart';

FallingWordStickersState _state(WidgetTester tester) =>
    tester.state(find.byType(FallingWordStickers));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FallingWordStickers(previewTime: t),
      loop: FallingWordStickers.loop,
      between: const [1.5, 2.3, 3.5],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a sticker is picked up, thrown, and 2 s later the pile returns',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const FallingWordStickersDemo()));
      await tester.pump();
      final model = _state(tester).model;
      final first = await framePixels(tester);
      await _play(
        tester,
        2,
      ); // the first beat: the floor gave way and the top words fell out
      expect(model.poses[5].y, greaterThan(portScreen.height));
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 4);
      expect(await framePixels(tester), equals(first)); // one loop later

      // Pick up "big" and throw it to the left.
      final big = Offset(model.poses[2].x, model.poses[2].y);
      final g = await tester.createGesture();
      await g.down(big, timeStamp: const Duration(milliseconds: 1));
      await tester.pump();
      expect(model.dragged, 2);
      for (var i = 1; i <= 8; i++) {
        await g.moveBy(
          const Offset(-20, -30),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(model.poses[2].y, lessThan(big.dy - 150));
      await g.up(timeStamp: const Duration(milliseconds: 140));
      final released = model.poses[2].y;
      await _play(tester, .1);
      expect(model.isDragging, isFalse);
      expect(
        model.poses[2].y,
        lessThan(released - 60),
      ); // thrown up with the finger's speed
      expect(model.playing, isFalse);
      await _play(tester, 2.5); // 2 s quiet, then the 0.6 s glide back
      expect(model.playing, isTrue);
      expect(model.loopTime, lessThan(.3));
      expect(model.poses[2].x, closeTo(model.stickers[2].rest.x, .01));

      // A tap makes a sticker hop.
      await tester.tapAt(Offset(model.poses[0].x, model.poses[0].y));
      await _play(tester, .1);
      final hop = [
        for (var i = 0; i < 6; i++) model.poses[i].y - model.stickers[i].rest.y,
      ].reduce((a, b) => a < b ? a : b);
      expect(hop, lessThan(-40));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: the pile stays at rest and does not move', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const FallingWordStickersDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    final model = _state(tester).model;
    await tester.tapAt(Offset(model.poses[2].x, model.poses[2].y));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the button calls onAction', (tester) async {
    await preparePort(tester);
    var taps = 0;
    await tester.pumpWidget(
      portView(FallingWordStickers(onAction: () => taps++)),
    );
    await tester.pump();
    await tester.tapAt(_state(tester).copy!.button.center);
    expect(taps, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
