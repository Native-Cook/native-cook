import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/iced_drink_switcher/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/iced_drink_switcher/iced_drink_switcher.dart';
import 'package:native_cook_free_flutter/blocks/details/iced_drink_switcher/motion.dart';
import 'package:native_cook_free_flutter/shared/paint_kit.dart';

import '../support/port_support.dart';

typedef _M = IcedDrinkSwitcherMotion;

String? _drink(WidgetTester tester) => tester
    .getSemantics(find.bySemanticsLabel('Drinks. Swipe to change.'))
    .getSemanticsData()
    .value;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('each drink holds 1.8 s and switches over 0.7 s', () {
    expect(_M.index(1.7), 0);
    expect(_M.index(2.15), closeTo(.5, 1e-9));
    expect(_M.index(2.5), 1);
    expect(_M.index(7.49), closeTo(3, 1e-4));
    expect(_M.offset(2, 0), -1);
    expect(_M.mixed(0, deep: true), rgb(0x2F6B2A));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: IcedDrinkSwitcherResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => IcedDrinkSwitcher(previewTime: t),
      loop: IcedDrinkSwitcher.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo switches to the cold brew after 1.8 s', (
    tester,
  ) async {
    await preparePort(tester, loadResources: IcedDrinkSwitcherResources.load);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(portView(const IcedDrinkSwitcherDemo()));
    await tester.pump();
    expect(_drink(tester), startsWith('Iced Matcha Latte'));
    await _frames(tester, 2.3);
    expect(_drink(tester), startsWith('Iced Cold Brew'));
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe moves one drink, holds, then the loop goes on', (
    tester,
  ) async {
    await preparePort(tester, loadResources: IcedDrinkSwitcherResources.load);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(portView(const IcedDrinkSwitcherDemo()));
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(300, 300));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-26, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_drink(tester), startsWith('Iced Cold Brew'));
    await gesture.up();
    await _frames(tester, 3);
    expect(_drink(tester), startsWith('Iced Cold Brew'));
    await _frames(tester, 1.5);
    expect(_drink(tester), startsWith('Iced Cocoa Cream'));
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the matcha, still', (tester) async {
    await preparePort(tester, loadResources: IcedDrinkSwitcherResources.load);
    await pumpAt(tester, (t) => IcedDrinkSwitcher(previewTime: t), 0);
    final rest = await framePixels(tester);
    await tester.pumpWidget(
      portView(const IcedDrinkSwitcherDemo(), reduced: true),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
