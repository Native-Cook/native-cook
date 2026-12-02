import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/film_negative_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/film_negative_card/film_negative_card.dart';
import 'package:native_cook_free_flutter/blocks/cards/film_negative_card/motion.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

FilmNegativeCardState _state(WidgetTester tester) =>
    tester.state(find.byType(FilmNegativeCard));

final _l = FncLayout(393, 852, 62, 34);

void main() {
  test(
    'the film slides on, shows the loupe, slides back and rests where it began',
    () {
      final a = FncPose(), b = FncPose();
      FncMotion.pose(0, a);
      FncMotion.pose(8, b);
      expect(b.on, closeTo(a.on, 1e-9));
      expect(a.on, FncMotion.restOn);
      FncMotion.pose(4, b);
      expect(b.on, closeTo(1, 1e-6));
      expect(b.loupe, closeTo(1, 1e-6));
      FncMotion.pose(6, b);
      expect(b.loupe, 0);
    },
  );

  testWidgets('paints every quarter of the film and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FilmNegativeCardResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FilmNegativeCard(previewTime: t),
      loop: FilmNegativeCard.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo slides the strip onto the light within two seconds',
    (tester) async {
      await preparePort(tester, loadResources: FilmNegativeCardResources.load);
      await tester.pumpWidget(portView(const FilmNegativeCardDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _frames(tester, 2);
      expect(tester.takeException(), isNull);
      expect(tester.hasRunningAnimations, isTrue);
      final v = _state(tester).view;
      expect(v.y, greaterThan(_l.homeY + 10));
      expect(v.lift, greaterThan(.3));
      expect(await framePixels(tester), isNot(equals(first)));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a drag lays the strip on the light, the loupe comes, then it returns',
    (tester) async {
      await preparePort(tester, loadResources: FilmNegativeCardResources.load);
      await tester.pumpWidget(portView(const FilmNegativeCard()));
      await tester.pump();
      final start = Offset(196, _l.homeY + _l.stripH / 2);
      final g = await tester.startGesture(start);
      for (var i = 1; i <= 10; i++) {
        await g.moveTo(start + Offset(0, i * 12.0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _frames(tester, 1);
      final v = _state(tester).view;
      expect(v.y, closeTo(_l.onY, 2));
      expect(v.loupe, greaterThan(.9));
      await _frames(tester, 2.6);
      expect(_state(tester).view.y, closeTo(_l.homeY, .5));
      await _frames(tester, .3);
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion rests the strip on the light', (tester) async {
    await preparePort(tester, loadResources: FilmNegativeCardResources.load);
    await tester.pumpWidget(
      portView(const FilmNegativeCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).view.y, closeTo(_l.onY, 3));
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
