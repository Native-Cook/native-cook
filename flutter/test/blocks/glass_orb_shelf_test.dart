import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_orb_shelf/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_orb_shelf/driver.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_orb_shelf/glass_orb_shelf.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_orb_shelf/motion.dart';

import '../support/port_support.dart';

const _loop = GlassOrbShelfMotion.loop;

GlassOrbShelfDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(GlassOrbShelf)) as dynamic).driver
        as GlassOrbShelfDriver;

GlassOrbShelfLayout _layout(WidgetTester tester) =>
    (tester.state(find.byType(GlassOrbShelf)) as dynamic).layout
        as GlassOrbShelfLayout;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: GlassOrbShelfResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => GlassOrbShelf(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlassOrbShelf(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pages to the second card', (tester) async {
    await preparePort(tester, loadResources: GlassOrbShelfResources.load);
    await tester.pumpWidget(portView(const GlassOrbShelfDemo()));
    await tester.pump();
    final d = _driver(tester);
    expect(d.look.offset, 0);
    await _frames(tester, 120);
    expect(
      d.look.offset,
      closeTo(1, .03),
    ); // 2 s: the first page turn has landed
    expect(d.look.spin, greaterThan(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag pages, a tap pops the orb, the loop comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassOrbShelfResources.load);
    await tester.pumpWidget(portView(const GlassOrbShelfDemo()));
    await tester.pump();
    final d = _driver(tester), l = _layout(tester);
    final g = await tester.startGesture(Offset(l.w / 2, l.cardTop + 98));
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        const Offset(-15, 0),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(d.look.offset, greaterThan(.3));
    await g.up(timeStamp: const Duration(milliseconds: 220));
    await _frames(tester, 50);
    expect(d.look.offset, closeTo(1, .02));
    await tester.tapAt(Offset(l.orbX, l.orbY));
    await _frames(tester, 6);
    expect(d.look.pop, greaterThan(.3));
    // 3 s after the last touch the loop restarts from its first page.
    await _frames(tester, 200);
    expect(
      d.isAuto(
        d.time(
          (tester.state(find.byType(GlassOrbShelf)) as dynamic).now as double,
        ),
      ),
      isTrue,
    );
    expect(d.look.offset, lessThan(.01));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first card', (tester) async {
    await preparePort(tester, loadResources: GlassOrbShelfResources.load);
    await tester.pumpWidget(portView(const GlassOrbShelfDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_driver(tester).look.offset, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
