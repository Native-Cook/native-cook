import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/zodiac_jelly_dish/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/zodiac_jelly_dish/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/zodiac_jelly_dish/zodiac_jelly_dish.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

ZodiacJellyDishState _state(WidgetTester tester) =>
    tester.state(find.byType(ZodiacJellyDish));

void main() {
  test('the scripted pull jiggles out before the loop ends', () {
    final j = ZjdJelly()..replay(1.7);
    expect(j.px, greaterThan(15));
    expect(j.py, greaterThan(20));
    j.replay(7.99);
    expect(j.px.abs() + j.py.abs() + j.sq.abs(), lessThan(0.05));
    final f = ZjdFrame()..t = 5.1;
    expect(f.added, greaterThan(0.3));
    expect(f.pulse, greaterThan(0.3));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ZodiacJellyDishResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ZodiacJellyDish(previewTime: t),
      loop: ZodiacJellyDish.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pulls the slab within two seconds', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ZodiacJellyDishResources.load);
    await tester.pumpWidget(portView(const ZodiacJellyDishDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 1.6);
    final j = _state(tester).frame.jelly;
    expect(j.px, greaterThan(10));
    await _frames(tester, .4);
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a pull stretches the slab, Add reads added and bounces it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ZodiacJellyDishResources.load);
    await tester.pumpWidget(portView(const ZodiacJellyDishDemo()));
    await tester.pump();
    final s = _state(tester);
    final gesture = await tester.startGesture(Offset(s.cx, s.cy));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(8, 6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.held, isTrue);
    expect(s.frame.jelly.px, greaterThan(20));
    await gesture.up();
    await _frames(tester, .3);
    expect(s.held, isFalse);
    final t = s.frame.t;
    await _frames(tester, 1);
    expect(s.frame.t, t, reason: 'the loop waits 2 s after a touch');

    await tester.tapAt(Offset(196.5, s.buyY + 23));
    await tester.pump();
    await _frames(tester, .5);
    expect(s.frame.added, greaterThan(.9));
    expect(s.frame.jelly.sq.abs() + s.frame.jelly.sv.abs(), greaterThan(0));
    await _frames(tester, 2.5);
    expect(s.frame.t, greaterThan(t));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the card still', (tester) async {
    await preparePort(tester, loadResources: ZodiacJellyDishResources.load);
    await tester.pumpWidget(
      portView(const ZodiacJellyDishDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final s = _state(tester);
    await tester.tapAt(Offset(196.5, s.buyY + 23));
    await tester.pump();
    await _frames(tester, 3);
    expect(s.frame.jelly.sv, 0);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
