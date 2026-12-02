import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/rising_tour_stack/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/rising_tour_stack/rising_tour_stack.dart';

import '../support/port_support.dart';

const _loop = RisingTourStackMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

RisingTourStackState _state(WidgetTester tester) =>
    tester.state(find.byType(RisingTourStack));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: RisingTourPhotos.load);
    for (final t in [
      0.0,
      1.0,
      4.95,
      5.6,
      _loop / 4,
      _loop / 2,
      _loop * 3 / 4,
      _loop,
    ]) {
      await pumpAt(tester, (t) => RisingTourStack(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => RisingTourStack(previewTime: t),
      loop: _loop,
      between: [1.0, 3.0, 5.6],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo throws the first card at 0.8 s', (
    tester,
  ) async {
    await preparePort(tester, loadResources: RisingTourPhotos.load);
    await tester.pumpWidget(portView(const RisingTourStackDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.shown.$1.at, 0);
    await _frames(tester, 2);
    final (model, at) = state.shown;
    expect(model.at, 1);
    expect(model.front.value(at), closeTo(1, .02));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a swipe up throws the front card; the loop restarts after the pause',
    (tester) async {
      await preparePort(tester, loadResources: RisingTourPhotos.load);
      int? changed;
      await tester.pumpWidget(
        portView(RisingTourStack(onChange: (i) => changed = i)),
      );
      await tester.pump();
      final state = _state(tester);
      final centre = tester.getCenter(find.byType(RisingTourStack));
      final gesture = await tester.startGesture(centre + const Offset(0, 80));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(
          const Offset(0, -15),
          timeStamp: Duration(milliseconds: 16 * (i + 1)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up(timeStamp: const Duration(milliseconds: 176));
      await _frames(tester, 1);
      expect(changed, 1);
      expect(state.live.at, 1);
      expect(state.filmTime, isNull);
      // Idle 2.5 s, the rest of the deck is thrown, the tail, and the film is back.
      await _frames(tester, 6);
      expect(state.filmTime, isNotNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds a dealt deck; like still works', (
    tester,
  ) async {
    await preparePort(tester, loadResources: RisingTourPhotos.load);
    await tester.pumpWidget(portView(const RisingTourStack(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final state = _state(tester);
    final origin =
        tester.getCenter(find.byType(RisingTourStack)) - const Offset(170, 300);
    await tester.tapAt(origin + RisingTourLayout.like.center);
    await tester.pump();
    expect(state.liked, {0});
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
