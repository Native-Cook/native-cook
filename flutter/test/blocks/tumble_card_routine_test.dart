import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/tumble_card_routine/demo.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/tumble_card_routine/motion.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/tumble_card_routine/tumble_card_routine.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TumbleCardRoutineState _state(WidgetTester tester) =>
    tester.state(find.byType(TumbleCardRoutine));

void main() {
  test('the script throws four cards and comes back to the first', () {
    final d = TcrDeck();
    TcrMotion.frame(0, d);
    expect(d.pos, 0);
    TcrMotion.frame(1.5, d);
    expect(d.pos, 1);
    expect(d.drop, greaterThan(0));
    TcrMotion.frame(3.8, d);
    expect(d.peek, 1);
    TcrMotion.frame(8.5, d);
    expect(d.pos, 4);
    final p = TcrPose();
    TcrMotion.frame(1.0, d);
    TcrMotion.pose(0, d, 0, 0, p);
    expect(p.role, 0);
    expect(p.streak, greaterThan(1));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TumbleCardRoutineResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TumbleCardRoutine(previewTime: t),
      loop: TumbleCardRoutine.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo throws the first card within two seconds', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TumbleCardRoutineResources.load);
    await tester.pumpWidget(portView(const TumbleCardRoutineDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isTrue);
    expect(_state(tester).deck.pos, 1);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe up throws the card, a held slot peeks, + nods', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TumbleCardRoutineResources.load);
    await tester.pumpWidget(portView(const TumbleCardRoutineDemo()));
    await tester.pump();
    final s = _state(tester);
    final scale = 393 / 402;
    final gesture = await tester.startGesture(const Offset(200, 380) * scale);
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, -16 * scale));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.live, isTrue);
    expect(s.position, greaterThan(.4));
    await gesture.up();
    await _frames(tester, 1.2);
    expect(s.position, closeTo(1, .01));

    final hold = await tester.startGesture(Offset(80, 600 + s.bottom) * scale);
    await _frames(tester, .6);
    expect(s.peek, greaterThan(.5));
    await hold.up();
    await _frames(tester, .6);
    expect(s.peek, 0);

    await tester.tapAt(Offset(201, 667 + s.bottom) * scale);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.nod, greaterThan(1));
    // Two quiet seconds hand the deck back to the loop.
    await _frames(tester, 2.6);
    expect(s.live, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Reduce Motion holds the rest; a swipe still changes cards at once',
    (tester) async {
      await preparePort(tester, loadResources: TumbleCardRoutineResources.load);
      await tester.pumpWidget(
        portView(const TumbleCardRoutineDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final s = _state(tester);
      await tester.dragFrom(const Offset(200, 380), const Offset(0, -80));
      await tester.pump();
      expect(s.position, 1);
      await _frames(tester, .5);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
